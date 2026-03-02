extends BaseEnemy

@export var approach_speed: float = 2.5
@export var lunge_speed: float = 14.0
@export var lunge_range: float = 5.0
@export var lunge_windup: float = 0.3
@export var lunge_duration: float = 0.4
@export var lunge_cooldown: float = 1.0

enum State { APPROACH, WINDUP, LUNGE, COOLDOWN }

var _state: State = State.APPROACH
var _state_timer: float = 0.0
var _lunge_direction: Vector3 = Vector3.ZERO
var _bob_time: float = 0.0
const BOB_SPEED := 3.0
const BOB_AMOUNT := 0.06


func _physics_process(delta: float) -> void:
	if _dying or not _target or not is_instance_valid(_target):
		return

	_check_paint_debuffs(delta)

	match _state:
		State.APPROACH:
			_do_approach(delta)
		State.WINDUP:
			_do_windup(delta)
		State.LUNGE:
			_do_lunge(delta)
		State.COOLDOWN:
			_do_cooldown(delta)

	_bob_time += delta
	var bob := sin(_bob_time * BOB_SPEED) * BOB_AMOUNT
	var mesh := _find_mesh()
	if mesh and _state == State.APPROACH:
		mesh.position.y = 0.6 + bob
		mesh.scale.y = 1.0 + bob
		mesh.scale.x = 1.0 - bob * 0.5
		mesh.scale.z = 1.0 - bob * 0.5


func _do_approach(_delta: float) -> void:
	var to_target := _target.global_position - global_position
	to_target.y = 0.0
	var dist := to_target.length()

	velocity = to_target.normalized() * approach_speed * _paint_speed_multiplier
	move_and_slide()

	if dist <= lunge_range:
		_enter_windup()


func _enter_windup() -> void:
	_state = State.WINDUP
	_state_timer = lunge_windup
	velocity = Vector3.ZERO
	var to_target := _target.global_position - global_position
	to_target.y = 0.0
	_lunge_direction = to_target.normalized()
	var mesh := _find_mesh()
	if mesh:
		var tw := create_tween()
		tw.tween_property(mesh, "scale", Vector3(1.3, 0.6, 1.3), lunge_windup)


func _do_windup(delta: float) -> void:
	_state_timer -= delta
	velocity = Vector3.ZERO
	if _state_timer <= 0.0:
		_enter_lunge()


func _enter_lunge() -> void:
	_state = State.LUNGE
	_state_timer = lunge_duration
	var mesh := _find_mesh()
	if mesh:
		mesh.scale = Vector3(0.7, 1.0, 1.4)
		if _lunge_direction.length() > 0.01:
			mesh.rotation.y = atan2(_lunge_direction.x, _lunge_direction.z)


func _do_lunge(delta: float) -> void:
	_state_timer -= delta
	velocity = _lunge_direction * lunge_speed * _paint_speed_multiplier
	move_and_slide()

	if _state_timer <= 0.0:
		_enter_cooldown()


func _enter_cooldown() -> void:
	_state = State.COOLDOWN
	_state_timer = lunge_cooldown
	velocity = Vector3.ZERO
	var mesh := _find_mesh()
	if mesh:
		var tw := create_tween()
		tw.tween_property(mesh, "scale", Vector3.ONE, 0.2)
		tw.parallel().tween_property(mesh, "rotation", Vector3.ZERO, 0.2)


func _do_cooldown(delta: float) -> void:
	_state_timer -= delta
	if _state_timer <= 0.0:
		_state = State.APPROACH
