extends Area3D

@export var speed: float = 15.0
@export var base_damage: float = 10.0
@export var lifetime: float = 3.0
@export var paint_color := Color(0.9, 0.1, 0.1, 1.0)
@export var paint_radius: float = 3.0

var _direction := Vector3.FORWARD
var _damage_multiplier: float = 1.0
var _age: float = 0.0


func setup(direction: Vector3, damage_multiplier: float = 1.0) -> void:
	_direction = direction.normalized()
	_damage_multiplier = damage_multiplier


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	global_position += _direction * speed * delta

	_age += delta
	if _age >= lifetime:
		queue_free()


func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group("enemies") and body.has_method("take_damage"):
		body.take_damage(base_damage * _damage_multiplier)

	# Paint the ground at impact point
	if PaintManager:
		PaintManager.stamp(global_position, paint_color, paint_radius)

	queue_free()
