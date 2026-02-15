extends CharacterBody3D

@export var move_speed: float = 3.0
@export var max_hp: float = 20.0
@export var contact_damage: float = 5.0
@export var stop_distance: float = 8.0
@export var retreat_distance: float = 10.0
@export var fire_rate: float = 1.2  # shots per second
@export var projectile_scene: PackedScene

var hp: float
var _target: CharacterBody3D
var _dying: bool = false
var _death_tween: Tween
var _fire_timer: float = 0.0

signal enemy_died(enemy: CharacterBody3D)


func _ready() -> void:
	hp = max_hp
	add_to_group("enemies")
	_find_player()
	if not projectile_scene:
		projectile_scene = preload("res://scenes/enemies/enemy_projectile.tscn")


func _find_player() -> void:
	await get_tree().process_frame
	var players := get_tree().get_nodes_in_group("player")
	if players.size() > 0:
		_target = players[0] as CharacterBody3D


func _physics_process(delta: float) -> void:
	if _dying or not _target or not is_instance_valid(_target):
		return

	var to_target := _target.global_position - global_position
	to_target.y = 0.0
	var dist := to_target.length()

	if dist > retreat_distance:
		# Chase player
		velocity = to_target.normalized() * move_speed
		move_and_slide()
	elif dist > stop_distance:
		# In the sweet spot — stand still and shoot
		velocity = Vector3.ZERO
		_try_fire(delta, to_target.normalized())
	else:
		# Too close — back up slightly
		velocity = -to_target.normalized() * move_speed * 0.5
		move_and_slide()
		_try_fire(delta, to_target.normalized())


func _try_fire(delta: float, aim_dir: Vector3) -> void:
	_fire_timer -= delta
	if _fire_timer <= 0.0:
		_fire(aim_dir)
		_fire_timer = 1.0 / fire_rate


func _fire(direction: Vector3) -> void:
	if not projectile_scene:
		return
	var proj := projectile_scene.instantiate() as Node3D
	get_tree().current_scene.add_child(proj)
	proj.global_position = global_position + Vector3(0, 0.5, 0)
	if proj.has_method("setup"):
		proj.setup(direction)


func take_damage(amount: float) -> void:
	if _dying:
		return
	hp -= amount
	_flash_hit()
	if hp <= 0.0:
		_die()


func _flash_hit() -> void:
	var mesh := _find_mesh()
	if not mesh:
		return
	var mat := mesh.get_active_material(0) as StandardMaterial3D
	if mat:
		var orig_color := mat.albedo_color
		mat.albedo_color = Color.WHITE
		await get_tree().create_timer(0.05).timeout
		if is_instance_valid(self) and mat:
			mat.albedo_color = orig_color


func _die() -> void:
	_dying = true
	remove_from_group("enemies")
	enemy_died.emit(self)
	_death_tween = create_tween()
	_death_tween.tween_property(self, "scale", Vector3.ZERO, 0.3).set_ease(Tween.EASE_IN)
	_death_tween.tween_callback(queue_free)


func _find_mesh() -> MeshInstance3D:
	for child in get_children():
		if child is MeshInstance3D:
			return child
	return null
