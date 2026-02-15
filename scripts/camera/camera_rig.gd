extends Node3D

@export var follow_target: NodePath
@export var follow_speed: float = 5.0
@export var offset := Vector3(10.6, 15.0, 10.6)

var _target: Node3D
var _camera: Camera3D


func _ready() -> void:
	if follow_target:
		_target = get_node(follow_target)
	_camera = $Camera3D as Camera3D


func _physics_process(delta: float) -> void:
	if not _target:
		return
	var target_pos := _target.global_position + offset
	global_position = global_position.lerp(target_pos, follow_speed * delta)

	# Always look at the player
	if _camera:
		_camera.look_at(_target.global_position, Vector3.UP)
