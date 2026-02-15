extends Area3D

@export var speed: float = 10.0
@export var damage: float = 8.0
@export var lifetime: float = 4.0

var _direction := Vector3.FORWARD
var _age: float = 0.0


func setup(direction: Vector3) -> void:
	_direction = direction.normalized()


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	global_position += _direction * speed * delta
	_age += delta
	if _age >= lifetime:
		queue_free()


func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group("player") and body.has_method("take_damage"):
		body.take_damage(damage)
	queue_free()
