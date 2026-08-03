extends Area3D

@export var speed: float = 10.0
@export var damage: float = 8.0
@export var lifetime: float = 4.0

var _direction := Vector3.FORWARD
var _age: float = 0.0
var _hit: bool = false


func setup(direction: Vector3) -> void:
	_direction = direction.normalized()


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	if _hit:
		return

	global_position += _direction * speed * delta

	_age += delta
	if _age >= lifetime:
		queue_free()
		return

	for body in get_overlapping_bodies():
		_handle_hit(body)
		return


func _on_body_entered(body: Node3D) -> void:
	_handle_hit(body)


func _handle_hit(body: Node3D) -> void:
	if _hit:
		return
	_hit = true

	# The shot must visibly land wherever it stops — a corruption-dark burst
	# at the contact point (owner playtest round 3: hits were mechanically
	# proven but invisible).
	ImpactVFX.burst(get_parent(), global_position, Color(0.35, 0.12, 0.4), 12, 0.9)

	if body.is_in_group("player") and body.has_method("take_damage"):
		body.take_damage(damage)

	queue_free()
