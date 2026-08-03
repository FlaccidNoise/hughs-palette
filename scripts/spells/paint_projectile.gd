extends Area3D

@export var speed: float = 15.0
@export var base_damage: float = 0.0
@export var lifetime: float = 3.0
@export var paint_color := Color(0.9, 0.1, 0.1, 1.0)
@export var paint_radius: float = 3.0
@export var apply_slow: bool = false
@export var apply_dot: bool = false

var _direction := Vector3.FORWARD
var _damage_multiplier: float = 1.0
var _age: float = 0.0
var _hit: bool = false


func setup(direction: Vector3, damage_multiplier: float = 1.0) -> void:
	_direction = direction.normalized()
	_damage_multiplier = damage_multiplier


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	if _hit:
		return

	global_position += _direction * speed * delta

	_age += delta
	if _age >= lifetime:
		ImpactVFX.burst(get_parent(), global_position, paint_color, 10, 1.0)
		if PaintManager:
			PaintManager.splatter(global_position, paint_color, paint_radius)
		if AudioManager:
			AudioManager.play_sfx("paint_splat", global_position)
		queue_free()
		return

	# Active overlap polling — backup for body_entered signal which can miss
	# with direct position changes on Area3D
	for body in get_overlapping_bodies():
		_handle_hit(body)
		return


func _on_body_entered(body: Node3D) -> void:
	_handle_hit(body)


func _handle_hit(body: Node3D) -> void:
	if _hit:
		return
	_hit = true

	# The shot must visibly die where it stops — without a pop at the contact
	# point the hit reads as a pass-through (owner playtests round 3 + 4).
	ImpactVFX.burst(get_parent(), global_position, paint_color, 14, 1.2)

	if body.is_in_group("enemies"):
		if base_damage > 0.0 and body.has_method("take_damage"):
			body.take_damage(base_damage * _damage_multiplier)
		if apply_slow and body.has_method("apply_slow"):
			body.apply_slow()
		if apply_dot and body.has_method("apply_dot"):
			body.apply_dot()
		if AudioManager:
			AudioManager.play_sfx("spell_impact", global_position)

	if PaintManager:
		PaintManager.splatter(
			global_position, paint_color, paint_radius, -1, Vector3.ZERO,
			body if body.is_in_group("enemies") else null
		)
	if AudioManager:
		AudioManager.play_sfx("paint_splat", global_position)

	queue_free()
