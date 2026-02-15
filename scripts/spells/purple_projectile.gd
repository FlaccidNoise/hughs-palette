extends Area3D

@export var speed: float = 10.0
@export var base_damage: float = 0.0
@export var lifetime: float = 3.0
@export var paint_color := Color(0.6, 0.1, 0.8, 1.0)
@export var paint_radius: float = 4.0

var _direction := Vector3.FORWARD
var _age: float = 0.0

func setup(direction: Vector3, damage_multiplier: float = 1.0) -> void:
	_direction = direction.normalized()

func _ready() -> void:
	body_entered.connect(_on_body_entered)

func _physics_process(delta: float) -> void:
	global_position += _direction * speed * delta
	_age += delta
	if _age >= lifetime:
		queue_free()

func _on_body_entered(body: Node3D) -> void:
	if PaintManager:
		PaintManager.stamp(global_position, paint_color, paint_radius)
	queue_free()
