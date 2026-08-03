class_name EmberProjectile
extends Area3D

## Ember Volley grenade — implements Orange T4 from spell-system-design.md.
##
## Gravity-affected arc projectile. On first ground contact (Y <= 0) it
## bounces with damped vertical velocity. On second ground contact OR after
## [lifetime] seconds it explodes: small AoE damage + orange paint splatter.

@export var speed: float = 14.0
@export var arc_gravity: float = 18.0  # `gravity` shadows Area3D's native property in 4.6 — parse error
@export var bounce_dampen: float = 0.55  # Fraction of vertical speed kept on bounce
@export var base_damage: float = 18.0
@export var explosion_radius: float = 2.5
@export var paint_color: Color = Color(1.0, 0.62, 0.26, 1.0)
@export var paint_radius: float = 2.5
@export var lifetime: float = 2.0

var _velocity: Vector3 = Vector3.ZERO
var _damage_multiplier: float = 1.0
var _age: float = 0.0
var _bounce_count: int = 0
var _exploded: bool = false


## Called by EmberVolleySkill to set launch velocity and player damage stat.
func setup(launch_velocity: Vector3, damage_multiplier: float = 1.0) -> void:
	_velocity = launch_velocity
	_damage_multiplier = damage_multiplier


func _ready() -> void:
	collision_layer = 8
	collision_mask = 6


func _physics_process(delta: float) -> void:
	if _exploded:
		return

	_age += delta
	if _age >= lifetime:
		_explode()
		return

	# Apply gravity
	_velocity.y -= arc_gravity * delta

	# Move
	global_position += _velocity * delta

	# Ground check (Y=0 is the floor plane)
	if global_position.y <= 0.0:
		global_position.y = 0.0
		if _bounce_count == 0:
			# First bounce — reflect vertical velocity with damping
			_velocity.y = absf(_velocity.y) * bounce_dampen
			_bounce_count += 1
		else:
			# Second ground contact — explode
			_explode()


func _explode() -> void:
	if _exploded:
		return
	_exploded = true

	# Damage all enemies in explosion radius
	var scene_tree := get_tree()
	if scene_tree:
		var enemies := scene_tree.get_nodes_in_group("enemies")
		for enemy: Node in enemies:
			if not enemy is Node3D:
				continue
			var e := enemy as Node3D
			var flat_dist: float = Vector3(
				e.global_position.x - global_position.x,
				0.0,
				e.global_position.z - global_position.z
			).length()
			if flat_dist <= explosion_radius and enemy.has_method("take_damage"):
				enemy.take_damage(base_damage * _damage_multiplier)

	if PaintManager:
		PaintManager.splatter(
			Vector3(global_position.x, 0.0, global_position.z),
			paint_color,
			paint_radius
		)

	queue_free()
