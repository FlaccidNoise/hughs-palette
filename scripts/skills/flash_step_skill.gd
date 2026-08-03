class_name FlashStepSkill
extends Skill

## Yellow T3 — Flash Step. Implements spell-system-design.md Yellow Tier 3.
##
## Short-range teleport to cursor position. Yellow paint explosion at both
## the origin AND the destination. Enemies caught in either explosion radius
## take damage. The player is moved instantly (no travel time).

@export var explosion_radius: float = 4.0
@export var base_damage: float = 20.0
@export var paint_color: Color = Color(0.99, 0.79, 0.34, 1.0)
@export var paint_radius: float = 4.0


func _init() -> void:
	skill_name = "Flash Step"
	color = &"yellow"
	cooldown = 6.0
	icon_color = Color(0.99, 0.79, 0.34)
	# Blink destination — Short (controller-input.md §2.2). This is the only
	# blink-range clamp now: the cast point arrives already limited to
	# max_range, so there is no second range value to disagree with it.
	max_range = RANGE_SHORT
	target_filter = TargetFilter.NONE


## Teleport the player to the target point. Paint and damage at both the origin
## and the destination.
func activate(owner_node: CharacterBody3D, ctx: CastContext) -> void:
	var origin: Vector3 = owner_node.global_position
	var destination: Vector3 = Vector3(ctx.target_pos.x, origin.y, ctx.target_pos.z)

	var damage: float = base_damage * damage_scale(owner_node)

	# Origin explosion — paint and damage
	_explode_at(origin, damage, owner_node)
	if PaintManager:
		PaintManager.splatter(
			origin, paint_color, paint_radius, PaintManager.PaintColor.YELLOW
		)

	# Teleport
	owner_node.global_position = destination

	# Destination explosion — paint and damage
	_explode_at(destination, damage, owner_node)
	if PaintManager:
		PaintManager.splatter(
			destination, paint_color, paint_radius, PaintManager.PaintColor.YELLOW
		)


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
