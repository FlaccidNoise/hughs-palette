class_name StaticJoltSkill
extends Skill

## Yellow T1 — Static Jolt. Implements spell-system-design.md Yellow Tier 1.
##
## Auto-targeting: deals instant restoration to the nearest enemy inside the
## acquire radius and splatters yellow paint at the impact point. It ignores
## the aim point entirely and plays identically on both devices
## (controller-input.md §2.2). With no enemy in range it paints the aim point.

## Acquire radius, canon 10 units (controller-input.md §2.2, "10 acquire").
@export var detection_range: float = RANGE_LONG
@export var base_damage: float = 15.0
@export var paint_radius: float = 2.0

const YELLOW_COLOR := Color(0.99, 0.79, 0.15, 1.0)


func _init() -> void:
	skill_name = "Static Jolt"
	color = &"yellow"
	cooldown = 1.5
	icon_color = Color(0.99, 0.79, 0.15)
	max_range = RANGE_LONG
	target_filter = TargetFilter.AUTO


## Finds the nearest enemy within [detection_range], deals instant damage, and
## splatters yellow paint at the impact point. Falls back to the aim point if
## no enemy is in range.
func activate(owner_node: CharacterBody3D, ctx: CastContext) -> void:
	var nearest := _find_nearest_enemy(owner_node)

	if nearest:
		var impact_pos := nearest.global_position
		if nearest.has_method("take_damage"):
			nearest.take_damage(base_damage * damage_scale(owner_node))
		if PaintManager:
			PaintManager.splatter(
				impact_pos, YELLOW_COLOR, paint_radius, PaintManager.PaintColor.YELLOW,
				Vector3.ZERO, nearest
			)
	elif PaintManager:
		# No enemies in range — still paint where the player aimed, so
		# positioning is rewarded rather than the cast being wasted.
		PaintManager.splatter(
			ctx.target_pos, YELLOW_COLOR, paint_radius, PaintManager.PaintColor.YELLOW
		)


## Returns the nearest enemy Node3D within [detection_range], or null.
func _find_nearest_enemy(owner_node: CharacterBody3D) -> Node3D:
	var enemies := owner_node.get_tree().get_nodes_in_group("enemies")
	var nearest: Node3D = null
	var nearest_dist_sq := detection_range * detection_range

	for enemy in enemies:
		if not is_instance_valid(enemy) or not enemy is Node3D:
			continue
		var dist_sq := owner_node.global_position.distance_squared_to(
			(enemy as Node3D).global_position
		)
		if dist_sq < nearest_dist_sq:
			nearest_dist_sq = dist_sq
			nearest = enemy as Node3D

	return nearest
