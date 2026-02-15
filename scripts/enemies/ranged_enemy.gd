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
var _paint_speed_multiplier: float = 1.0
var _paint_dot_timer: float = 0.0
var _direct_slow_timer: float = 0.0
var _direct_dot_timer: float = 0.0

# Paint debuff constants
const BLUE_SLOW_MULTIPLIER := 0.5
const PURPLE_DOT_DPS := 3.0
const RED_DOT_DPS := 5.0
const PAINT_SAMPLE_INTERVAL := 0.2
const MIN_PAINT_ALPHA := 0.2
const COLOR_THRESHOLD := 0.3
const DIRECT_SLOW_DURATION := 3.0
const DIRECT_DOT_DURATION := 5.0
const DIRECT_DOT_DPS := 3.0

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

	_check_paint_debuffs(delta)

	var to_target := _target.global_position - global_position
	to_target.y = 0.0
	var dist := to_target.length()

	if dist > retreat_distance:
		# Chase player
		velocity = to_target.normalized() * move_speed * _paint_speed_multiplier
		move_and_slide()
	elif dist > stop_distance:
		# In the sweet spot — stand still and shoot
		velocity = Vector3.ZERO
		_try_fire(delta, to_target.normalized())
	else:
		# Too close — back up slightly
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


func _find_mesh() -> MeshInstance3D:
	for child in get_children():
		if child is MeshInstance3D:
			return child
	return null
