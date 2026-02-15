extends BaseEnemy

@export var move_speed: float = 3.0
@export var stop_distance: float = 8.0
@export var retreat_distance: float = 10.0
@export var fire_rate: float = 1.2
@export var projectile_scene: PackedScene

var _fire_timer: float = 0.0


func _on_ready() -> void:
	if not projectile_scene:
		projectile_scene = preload("res://scenes/enemies/enemy_projectile.tscn")


func _physics_process(delta: float) -> void:
	if _dying or not _target or not is_instance_valid(_target):
		return

	_check_paint_debuffs(delta)

	var to_target := _target.global_position - global_position
	to_target.y = 0.0
	var dist := to_target.length()

	if dist > retreat_distance:
		velocity = to_target.normalized() * move_speed * _paint_speed_multiplier
		move_and_slide()
	elif dist > stop_distance:
		velocity = Vector3.ZERO
		_try_fire(delta, to_target.normalized())
	else:
		velocity = -to_target.normalized() * move_speed * 0.5 * _paint_speed_multiplier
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
