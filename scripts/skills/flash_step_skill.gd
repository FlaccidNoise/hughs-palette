class_name FlashStepSkill
extends Skill

## Yellow T3 — Flash Step. Implements spell-system-design.md Yellow Tier 3.
##
## Short-range teleport to cursor position. Yellow paint explosion at both
## the origin AND the destination. Enemies caught in either explosion radius
## take damage. The player is moved instantly (no travel time).

@export var max_blink_range: float = 12.0
@export var explosion_radius: float = 4.0
@export var base_damage: float = 20.0
@export var paint_color: Color = Color(0.99, 0.79, 0.34, 1.0)
@export var paint_radius: float = 4.0


func _init() -> void:
	skill_name = "Flash Step"
	cooldown = 6.0
	icon_color = Color(0.99, 0.79, 0.34)


## Teleport the player toward target_pos, clamped to max_blink_range.
## Paint and damage at both origin and destination.
func activate(owner_node: CharacterBody3D, target_pos: Vector3) -> void:
	var origin: Vector3 = owner_node.global_position

	# Clamp destination to max blink range
	var to_target: Vector3 = target_pos - origin
	to_target.y = 0.0
	if to_target.length() > max_blink_range:
		to_target = to_target.normalized() * max_blink_range
	var destination: Vector3 = Vector3(
		origin.x + to_target.x,
		origin.y,
		origin.z + to_target.z
	)

	var damage: float = base_damage * owner_node.get_stat(&"damage")

	# Origin explosion — paint and damage
	_explode_at(origin, damage, owner_node)
	if PaintManager:
		PaintManager.splatter(origin, paint_color, paint_radius)

	# Teleport
	owner_node.global_position = destination

	# Destination explosion — paint and damage
	_explode_at(destination, damage, owner_node)
	if PaintManager:
		PaintManager.splatter(destination, paint_color, paint_radius)


## Deal [damage] to all enemies within explosion_radius of [center].
## Skips the player node itself.
func _explode_at(center: Vector3, damage: float, owner_node: CharacterBody3D) -> void:
	var enemies := owner_node.get_tree().get_nodes_in_group("enemies")
	for enemy: Node in enemies:
		if not enemy is Node3D:
			continue
		var e := enemy as Node3D
		var flat_dist: float = Vector3(
			e.global_position.x - center.x,
			0.0,
			e.global_position.z - center.z
		).length()
		if flat_dist <= explosion_radius and enemy.has_method("take_damage"):
			enemy.take_damage(damage)
