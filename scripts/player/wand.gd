extends Node3D

@export var fire_rate: float = 3.0  # shots per second
@export var projectile_scene: PackedScene
@export var detection_range: float = 20.0

var _fire_timer: float = 0.0
var _player: CharacterBody3D


func _ready() -> void:
	_player = get_parent() as CharacterBody3D


func _physics_process(delta: float) -> void:
	if not _player or _player.is_dead:
		return

	_fire_timer -= delta
	if _fire_timer > 0.0:
		return

	var target := _find_nearest_enemy()
	if target:
		_fire_at(target)
		_fire_timer = 1.0 / (fire_rate * _player.get_stat(&"attack_speed"))


func _find_nearest_enemy() -> Node3D:
	var enemies := get_tree().get_nodes_in_group("enemies")
	var nearest: Node3D = null
	var nearest_dist := detection_range * detection_range

	for enemy in enemies:
		if not is_instance_valid(enemy) or not enemy is Node3D:
			continue
		var dist_sq := _player.global_position.distance_squared_to(enemy.global_position)
		if dist_sq < nearest_dist:
			nearest_dist = dist_sq
			nearest = enemy

	return nearest


func _fire_at(target: Node3D) -> void:
	if not projectile_scene:
		return

	var projectile := projectile_scene.instantiate() as Node3D
	get_tree().current_scene.add_child(projectile)
	projectile.global_position = _player.global_position + Vector3(0, 0.5, 0)

	var direction := (target.global_position - _player.global_position).normalized()
	direction.y = 0.0
	direction = direction.normalized()

	if projectile.has_method("setup"):
		projectile.setup(direction, _player.get_stat(&"damage"))
