class_name VineTetherSkill
extends Skill

## Green T2 — Vine Tether. Implements spell-system-design.md Green Tier 2.
##
## Latches a green vine onto the enemy the cast resolved onto, or failing that
## the nearest enemy to the target point. While tethered, all restoration dealt
## to that enemy heals the player for heal_fraction. Green paint accumulates at
## the enemy's position each tick.

## Fallback scan radius, used only when the cast resolved no enemy. Matches the
## Medium cast range so the fallback can never reach further than the aim can.
@export var initial_search_radius: float = RANGE_MEDIUM

var _tether_scene: PackedScene = preload("res://scenes/spells/vine_tether.tscn")


func _init() -> void:
	skill_name = "Vine Tether"
	color = &"green"
	cooldown = 8.0
	icon_color = Color(0.18, 0.84, 0.45)
	# Tether — Medium (controller-input.md §2.2).
	max_range = RANGE_MEDIUM
	target_filter = TargetFilter.ENEMY


## Tether the enemy the cast resolved onto. With no resolved enemy, fall back to
## the nearest enemy to the target point (§2.2: "snapped enemy is the tether
## target, else first enemy the beam crosses").
func activate(owner_node: CharacterBody3D, ctx: CastContext) -> void:
	var target := ctx.snapped_enemy
	if not target or not is_instance_valid(target):
		target = _find_nearest_enemy_to_cursor(owner_node, ctx.target_pos)
	if not target:
		return

	var tether := _tether_scene.instantiate() as Node3D
	owner_node.get_tree().current_scene.add_child(tether)

	if tether.has_method("setup"):
		tether.setup(owner_node, target)


func _find_nearest_enemy_to_cursor(
	owner_node: CharacterBody3D, cursor_pos: Vector3
) -> Node3D:
	var enemies := owner_node.get_tree().get_nodes_in_group("enemies")
	var best: Node3D = null
	var best_dist: float = INF

	for enemy: Node in enemies:
		if not enemy is Node3D:
			continue
		var e := enemy as Node3D
		# Must be reachable — within the player's initial scan range
		if e.global_position.distance_to(owner_node.global_position) > initial_search_radius:
			continue
		var dist_to_cursor: float = Vector3(
			e.global_position.x, 0.0, e.global_position.z
		).distance_to(Vector3(cursor_pos.x, 0.0, cursor_pos.z))
		if dist_to_cursor < best_dist:
			best_dist = dist_to_cursor
			best = e

	return best
