extends CharacterBody3D

@export var move_speed: float = 8.0

# Isometric rotation: camera is rotated 45 degrees around Y
# so we rotate input to match
const ISO_ANGLE := deg_to_rad(-45.0)
const ISO_COS := cos(ISO_ANGLE)
const ISO_SIN := sin(ISO_ANGLE)

var max_hp: float = 100.0
var hp: float = 100.0
var damage_multiplier: float = 1.0
var speed_multiplier: float = 1.0
var attack_speed_multiplier: float = 1.0
var is_dead: bool = false

signal health_changed(current_hp: float, max_hp: float)
signal player_died


func _physics_process(_delta: float) -> void:
	if is_dead:
		return

	var input := Vector2.ZERO
	input.x = Input.get_axis("move_left", "move_right")
	input.y = Input.get_axis("move_up", "move_down")
	input = input.normalized()

	# Rotate input vector to match isometric camera orientation
	var rotated_x := input.x * ISO_COS - input.y * ISO_SIN
	var rotated_y := input.x * ISO_SIN + input.y * ISO_COS

	velocity = Vector3(rotated_x, 0.0, rotated_y) * move_speed * speed_multiplier
	move_and_slide()


func take_damage(amount: float) -> void:
	if is_dead:
		return
	hp = max(0.0, hp - amount)
	health_changed.emit(hp, max_hp)
	if hp <= 0.0:
		is_dead = true
		player_died.emit()


func heal(amount: float) -> void:
	if is_dead:
		return
	hp = min(max_hp, hp + amount)
	health_changed.emit(hp, max_hp)
