class_name OrangeBlastSkill
extends Skill

const ORANGE_COLOR := Color(0.95, 0.5, 0.05, 1.0)
const PAINT_RADIUS := 5.0
const BLAST_DAMAGE := 15.0
const BLAST_RANGE := 5.0


func _init() -> void:
	skill_name = "Fire Blast"
	cooldown = 12.0
	icon_color = Color(0.95, 0.5, 0.05)


func activate(owner_node: CharacterBody3D, _target_pos: Vector3) -> void:
	var origin := owner_node.global_position

	if PaintManager:
		PaintManager.splatter(origin, ORANGE_COLOR, PAINT_RADIUS)

	var enemies := owner_node.get_tree().get_nodes_in_group("enemies")
	for enemy in enemies:
		if not is_instance_valid(enemy) or not enemy is Node3D:
			continue
		if origin.distance_to(enemy.global_position) <= BLAST_RANGE and enemy.has_method("take_damage"):
			enemy.take_damage(BLAST_DAMAGE * owner_node.get_stat(&"damage"))
