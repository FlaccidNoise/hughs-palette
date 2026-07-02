class_name StaticJoltSkill
extends Skill

## Yellow T1 — Static Jolt (docs/spell-system-design.md)
## Auto-targeting: deals instant restoration damage to the nearest enemy
## within range and splatters yellow paint at the impact point.
## If no enemy is in range, splatters yellow paint at the cursor position.

@export var detection_range: float = 12.0
@export var base_damage: float = 15.0
@export var paint_radius: float = 2.0

const YELLOW_COLOR := Color(0.99, 0.79, 0.15, 1.0)


func _init() -> void:
	skill_name = "Static Jolt"
	cooldown = 1.5
	icon_color = Color(0.99, 0.79, 0.15)


## Finds the nearest enemy within [detection_range], deals instant damage,
## and splatters yellow paint at the impact point. Falls back to cursor if
## no enemy is in range.
func activate(owner_node: CharacterBody3D, target_pos: Vector3) -> void:
	var nearest := _find_nearest_enemy(owner_node)

	if nearest:
		var impact_pos := nearest.global_position
		if nearest.has_method("take_damage"):
			nearest.take_damage(base_damage * owner_node.get_stat(&"damage"))
		if PaintManager:
			PaintManager.splatter(impact_pos, YELLOW_COLOR, paint_radius)
	else:
		# Fallback: no enemies in range — still paint at cursor to reward positioning
		if PaintManager:
			PaintManager.splatter(target_pos, YELLOW_COLOR, paint_radius)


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
