extends CharacterBody3D

@export var approach_speed: float = 2.5
@export var lunge_speed: float = 14.0
@export var max_hp: float = 30.0
@export var contact_damage: float = 15.0
@export var damage_interval: float = 0.5
@export var lunge_range: float = 5.0
@export var lunge_windup: float = 0.3
@export var lunge_duration: float = 0.4
@export var lunge_cooldown: float = 1.0

enum State { APPROACH, WINDUP, LUNGE, COOLDOWN }

var hp: float
var _target: CharacterBody3D
var _damage_timer: float = 0.0
var _dying: bool = false
var _death_tween: Tween
var _state: State = State.APPROACH
var _state_timer: float = 0.0
var _lunge_direction: Vector3 = Vector3.ZERO
var _paint_speed_multiplier: float = 1.0
var _paint_dot_timer: float = 0.0

# Paint debuff constants
const BLUE_SLOW_MULTIPLIER := 0.5
const PURPLE_DOT_DPS := 3.0
const RED_DOT_DPS := 5.0
const PAINT_SAMPLE_INTERVAL := 0.2
const MIN_PAINT_ALPHA := 0.2
const COLOR_THRESHOLD := 0.3

# Direct projectile debuffs
const DIRECT_SLOW_DURATION := 3.0
const DIRECT_DOT_DURATION := 5.0
const DIRECT_DOT_DPS := 3.0

var _direct_slow_timer: float = 0.0
var _direct_dot_timer: float = 0.0

signal enemy_died(enemy: CharacterBody3D)


func _ready() -> void:
	hp = max_hp
	add_to_group("enemies")
	_find_player()


func _find_player() -> void:
	await get_tree().process_frame
	var players := get_tree().get_nodes_in_group("player")
	if players.size() > 0:
		_target = players[0] as CharacterBody3D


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


func apply_slow() -> void:
	_direct_slow_timer = DIRECT_SLOW_DURATION


func apply_dot() -> void:
	_direct_dot_timer = DIRECT_DOT_DURATION


func _check_paint_debuffs(delta: float) -> void:
	_paint_speed_multiplier = 1.0

	# Direct projectile slow
	if _direct_slow_timer > 0.0:
		_direct_slow_timer -= delta
		_paint_speed_multiplier = BLUE_SLOW_MULTIPLIER

	# Direct projectile DoT
	if _direct_dot_timer > 0.0:
		_direct_dot_timer -= delta
		take_damage(DIRECT_DOT_DPS * delta)

	if not PaintManager:
		return

	var color := PaintManager.get_color_at_world_pos(global_position)
	if color.a < MIN_PAINT_ALPHA:
		return

	# Blue paint = slow
	var is_blue := color.b > COLOR_THRESHOLD and color.b > color.r * 2.0 and color.b > color.g * 2.0
	if is_blue:
		_paint_speed_multiplier = BLUE_SLOW_MULTIPLIER

	# Purple paint = damage over time
	var is_purple := color.r > COLOR_THRESHOLD and color.b > COLOR_THRESHOLD and color.g < COLOR_THRESHOLD
	if is_purple:
		_paint_dot_timer -= delta
		if _paint_dot_timer <= 0.0:
			take_damage(PURPLE_DOT_DPS * PAINT_SAMPLE_INTERVAL)
			_paint_dot_timer = PAINT_SAMPLE_INTERVAL

	# Red paint = damage over time
	var is_red := color.r > COLOR_THRESHOLD and color.r > color.g * 2.0 and color.r > color.b * 2.0
	if is_red:
		take_damage(RED_DOT_DPS * delta)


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
	# Lock in the lunge direction at start of windup
	var to_target := _target.global_position - global_position
	to_target.y = 0.0
	_lunge_direction = to_target.normalized()
	# Visual telegraph: slight crouch (scale down Y, widen)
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
	# Stretch in movement direction for visual impact
	var mesh := _find_mesh()
	if mesh:
		mesh.scale = Vector3(0.7, 1.0, 1.4)
		# Rotate mesh to align stretch with lunge direction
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
	# Reset mesh scale
	var mesh := _find_mesh()
	if mesh:
		var tw := create_tween()
		tw.tween_property(mesh, "scale", Vector3.ONE, 0.2)
		tw.parallel().tween_property(mesh, "rotation", Vector3.ZERO, 0.2)


func _do_cooldown(delta: float) -> void:
	_state_timer -= delta
	if _state_timer <= 0.0:
		_state = State.APPROACH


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


func _on_player_contact(player: CharacterBody3D, delta: float) -> void:
	_damage_timer -= delta
	if _damage_timer <= 0.0:
		player.take_damage(contact_damage)
		_damage_timer = damage_interval
