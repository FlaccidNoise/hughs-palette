class_name VineTetherSkill
extends Skill

## Green T2 — Vine Tether. Implements spell-system-design.md Green Tier 2.
##
## Latches a green vine onto the nearest enemy to the cursor (within
## initial_search_radius of the player). While tethered, all restoration
## dealt to that enemy heals the player for heal_fraction. Green paint
## accumulates at the enemy's position each tick.

@export var initial_search_radius: float = 10.0

var _tether_scene: PackedScene = preload("res://scenes/spells/vine_tether.tscn")


func _init() -> void:
	skill_name = "Vine Tether"
	cooldown = 8.0
	icon_color = Color(0.18, 0.84, 0.45)


## Find the enemy nearest to target_pos (within initial_search_radius of the
## player) and spawn a life-drain tether between them.
func activate(owner_node: CharacterBody3D, target_pos: Vector3) -> void:
	var target := _find_nearest_enemy_to_cursor(owner_node, target_pos)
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
