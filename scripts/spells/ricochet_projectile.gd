class_name RicochetProjectile
extends Area3D

## Ricochet Bolt projectile — implements Red T2 from spell-system-design.md.
##
## Bounces off walls up to [max_bounces] times using raycast wall detection.
## Pierces through enemies (does not stop on hit). Each bounce increases
## restoration power by [damage_increase_per_bounce]. Paints red at every
## impact point.

@export var speed: float = 18.0
@export var base_damage: float = 18.0
@export var lifetime: float = 4.0
@export var paint_color: Color = Color(0.9, 0.1, 0.1, 1.0)
@export var paint_radius: float = 2.5
@export var max_bounces: int = 3
@export var damage_increase_per_bounce: float = 0.25

var _direction: Vector3 = Vector3.FORWARD
var _damage_multiplier: float = 1.0
var _bounce_count: int = 0
var _age: float = 0.0
# Track enemies already pierced this flight segment to avoid double-hits
var _pierced_enemies: Array[Node] = []


## Called by RicochetBoltSkill to set travel direction and player damage stat.
func setup(direction: Vector3, damage_multiplier: float = 1.0) -> void:
	_direction = direction.normalized()
	_direction.y = 0.0
	_direction = _direction.normalized()
	_damage_multiplier = damage_multiplier


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	_age += delta
	if _age >= lifetime:
		_despawn()
		return

	# Wall-bounce via raycast — cast ahead by the movement step plus a small
	# margin so we catch surfaces before embedding into them.
	var space_state := get_world_3d().direct_space_state
	var ray_params := PhysicsRayQueryParameters3D.create(
		global_position,
		global_position + _direction * (speed * delta + 0.25)
	)
	# Mask 4 = world geometry (arena walls/props all sit on layer 4).
	# Enemies (layer 2) are excluded — the bolt pierces them via overlap.
	ray_params.collision_mask = 4
	ray_params.exclude = [self]
	var result := space_state.intersect_ray(ray_params)

	if result and _bounce_count < max_bounces:
		# Reflect direction off the wall normal (keep Y=0 for flat arenas)
		var normal: Vector3 = result["normal"]
		normal.y = 0.0
		if normal.length_squared() > 0.001:
			normal = normal.normalized()
			# bounce(), not reflect() — Godot's reflect() mirrors across the
			# plane and leaves a head-on direction unchanged.
			_direction = _direction.bounce(normal)
			_direction.y = 0.0
			_direction = _direction.normalized()

		var hit_pos: Vector3 = result["position"]
		if PaintManager:
			# The bounce raycast knows the wall normal — the splat decal lands
			# exactly on the surface that was struck.
			PaintManager.splatter(
				hit_pos, paint_color, paint_radius, -1, normal, result["collider"]
			)

		_bounce_count += 1
		# Boost damage multiplier on each bounce
		_damage_multiplier *= (1.0 + damage_increase_per_bounce)
		# Clear pierce memory — new flight segment can re-hit the same enemies
		_pierced_enemies.clear()
	elif result:
		# Out of bounces — stop at the wall, and paint the wall that stopped
		# it rather than the air in front of it (#464).
		_despawn(result["position"], result["normal"], result["collider"])
		return

	global_position += _direction * speed * delta

	# Check for enemy overlaps (pierce — do NOT stop, just deal damage and mark)
	for body in get_overlapping_bodies():
		if body.is_in_group("enemies") and body not in _pierced_enemies:
			_pierced_enemies.append(body)
			if base_damage > 0.0 and body.has_method("take_damage"):
				body.take_damage(base_damage * _damage_multiplier)
			if PaintManager:
				PaintManager.splatter(
					body.global_position, paint_color, paint_radius, -1, Vector3.ZERO, body
				)


func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group("enemies") and body not in _pierced_enemies:
		_pierced_enemies.append(body)
		if base_damage > 0.0 and body.has_method("take_damage"):
			body.take_damage(base_damage * _damage_multiplier)
		if PaintManager:
			PaintManager.splatter(
				body.global_position, paint_color, paint_radius, -1, Vector3.ZERO, body
			)


## hit_pos/hit_normal/hit_body describe the surface the bolt died against;
## leave them out when it simply timed out in the open.
func _despawn(
	hit_pos := Vector3.ZERO, hit_normal := Vector3.ZERO, hit_body: Node = null
) -> void:
	if PaintManager:
		var struck := hit_normal != Vector3.ZERO
		PaintManager.splatter(
			hit_pos if struck else global_position, paint_color, paint_radius,
			-1, hit_normal, hit_body
		)
	queue_free()
