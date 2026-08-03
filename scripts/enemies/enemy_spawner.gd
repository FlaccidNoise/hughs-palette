extends Node3D

# Implements enemy spawning for Hugh's Palette.
# Supports single-enemy spawning (legacy auto-loop) and squad-based spawning
# driven externally by WaveManager. When WaveManager calls spawn_squad(), it
# stops the internal _process loop first to prevent double-spawning.
# Design ref: docs/enemy-design.md

@export var enemy_scene: PackedScene
@export var ranged_enemy_scene: PackedScene
@export var initial_spawn_interval: float = 3.0
@export var min_spawn_interval: float = 0.5
@export var spawn_acceleration: float = 0.95
@export var min_spawn_distance: float = 12.0
@export var max_spawn_distance: float = 20.0
@export var max_enemies: int = 30
@export var ranged_spawn_chance: float = 0.35

## Squad definitions: each key maps to blob and ranged enemy counts.
## Tune counts here; WaveManager selects which squads to use per wave.
const SQUADS: Dictionary = {
	"rush":     {"blob": 4, "ranged": 0},
	"flankers": {"blob": 1, "ranged": 2},
	"mixed":    {"blob": 2, "ranged": 1},
	"skirmish": {"blob": 0, "ranged": 3},
	"horde":    {"blob": 6, "ranged": 0},
	"ambush":   {"blob": 2, "ranged": 2},
}

## Max random XZ offset per squad member so they do not stack (meters).
const SQUAD_SPREAD_RADIUS: float = 1.5

var _spawn_timer: float = 0.0
var _current_interval: float
var _player: Node3D
var _active_enemies: int = 0
var _level_bounds: AABB
var _hp_multiplier: float = 1.0
var _damage_multiplier: float = 1.0
## Lifetime count of enemies this spawner spawned that were restored — the
## run summary's headline number.
var total_restored: int = 0


func configure(min_dist: float, max_dist: float, max_count: int, bounds: AABB = AABB()) -> void:
	min_spawn_distance = min_dist
	max_spawn_distance = max_dist
	max_enemies = max_count
	_level_bounds = bounds


## Per-wave scaling (docs/combat-math.md): HP ×1.12^wave, damage ×1.05^wave.
func set_wave_scaling(hp_multiplier: float, damage_multiplier: float) -> void:
	_hp_multiplier = hp_multiplier
	_damage_multiplier = damage_multiplier


func _ready() -> void:
	_current_interval = initial_spawn_interval
	_spawn_timer = 3.0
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


## Public single-enemy spawn. Backward-compatible wrapper around _spawn_enemy().
func spawn_enemy() -> void:
	_spawn_enemy()


## Spawns all members of the named squad clustered around a shared ring
## anchor point. Each member is offset by up to SQUAD_SPREAD_RADIUS so they
## do not overlap. Respects max_enemies — partial spawns are allowed.
## Returns the number of enemies actually instantiated.
func spawn_squad(squad_name: String) -> int:
	if not SQUADS.has(squad_name):
		push_warning("EnemySpawner: Unknown squad '%s'" % squad_name)
		return 0

	if not _player or not is_instance_valid(_player):
		return 0

	var squad_def: Dictionary = SQUADS[squad_name]
	var blob_count: int = squad_def.get("blob", 0)
	var ranged_count: int = squad_def.get("ranged", 0)

	# All squad members share one ring angle for visual cohesion.
	var angle: float = randf() * TAU
	var dist: float = randf_range(min_spawn_distance, max_spawn_distance)
	var anchor: Vector3 = _player.global_position + Vector3(
		cos(angle) * dist, 0.0, sin(angle) * dist
	)
	anchor = _clamp_to_bounds(anchor)

	var spawned: int = 0

	for _i in blob_count:
		if _active_enemies >= max_enemies:
			break
		if not enemy_scene:
			break
		_instantiate_enemy(enemy_scene, _spread_from(anchor))
		spawned += 1

	for _i in ranged_count:
		if _active_enemies >= max_enemies:
			break
		if not ranged_enemy_scene:
			break
		_instantiate_enemy(ranged_enemy_scene, _spread_from(anchor))
		spawned += 1

	return spawned


## Spawns one wave-scaled enemy of the given scene at an exact spot, clamped
## to arena bounds. The DevTools/test seam — same path squads use.
func spawn_at(scene: PackedScene, world_pos: Vector3) -> CharacterBody3D:
	return _instantiate_enemy(scene, _clamp_to_bounds(world_pos))


func stop() -> void:
	set_process(false)


func start() -> void:
	_spawn_timer = initial_spawn_interval
	_current_interval = initial_spawn_interval
	set_process(true)


func get_active_enemy_count() -> int:
	return _active_enemies


func clear_all_enemies() -> void:
	var enemies := get_tree().get_nodes_in_group("enemies")
	for enemy in enemies:
		if is_instance_valid(enemy) and enemy.has_method("take_damage"):
			enemy.take_damage(99999.0)
	_active_enemies = 0


# --- Private ---


func _spawn_enemy() -> void:
	var scene: PackedScene
	if ranged_enemy_scene and randf() < ranged_spawn_chance:
		scene = ranged_enemy_scene
	else:
		scene = enemy_scene

	if not scene:
		return

	var angle: float = randf() * TAU
	var dist: float = randf_range(min_spawn_distance, max_spawn_distance)
	var spawn_pos: Vector3 = _player.global_position + Vector3(
		cos(angle) * dist, 0.0, sin(angle) * dist
	)
	_instantiate_enemy(scene, _clamp_to_bounds(spawn_pos))


func _instantiate_enemy(scene: PackedScene, world_pos: Vector3) -> CharacterBody3D:
	var enemy := scene.instantiate() as CharacterBody3D
	# Scale BEFORE add_child so base_enemy._ready() seeds hp from the scaled max.
	enemy.max_hp *= _hp_multiplier
	if "contact_damage" in enemy:
		enemy.contact_damage *= _damage_multiplier
	if "projectile_damage" in enemy:
		enemy.projectile_damage *= _damage_multiplier
	get_tree().current_scene.add_child(enemy)
	enemy.global_position = world_pos
	_active_enemies += 1
	enemy.enemy_restored.connect(_on_enemy_restored)
	return enemy


func _spread_from(anchor: Vector3) -> Vector3:
	var offset := Vector3(
		randf_range(-SQUAD_SPREAD_RADIUS, SQUAD_SPREAD_RADIUS),
		0.0,
		randf_range(-SQUAD_SPREAD_RADIUS, SQUAD_SPREAD_RADIUS)
	)
	return _clamp_to_bounds(anchor + offset)


func _clamp_to_bounds(pos: Vector3) -> Vector3:
	var result: Vector3 = pos
	result.y = 0.0
	if _level_bounds.size.length() > 0.0:
		result.x = clampf(result.x, _level_bounds.position.x, _level_bounds.end.x)
		result.z = clampf(result.z, _level_bounds.position.z, _level_bounds.end.z)
	return result


func _on_enemy_restored(_enemy: CharacterBody3D) -> void:
	_active_enemies -= 1
	total_restored += 1
