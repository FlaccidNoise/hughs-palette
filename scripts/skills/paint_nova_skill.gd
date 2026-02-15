class_name PaintNovaSkill
extends Skill

@export var nova_radius: float = 5.0
@export var nova_damage: float = 20.0
@export var paint_color := Color(0.1, 0.3, 0.9, 1.0)
@export var paint_radius: float = 4.0


func _init() -> void:
	skill_name = "Paint Nova"
	cooldown = 3.0
	icon_color = Color(0.1, 0.3, 0.9)


func activate(owner_node: CharacterBody3D, _target_pos: Vector3) -> void:
	var origin := owner_node.global_position

	# Stamp blue paint at player position
	if PaintManager:
		PaintManager.splatter(origin, paint_color, paint_radius)

	# Damage all enemies within nova_radius
	var enemies := owner_node.get_tree().get_nodes_in_group("enemies")
	for enemy in enemies:
		if not is_instance_valid(enemy) or not enemy is Node3D:
			continue
		var dist := origin.distance_to(enemy.global_position)
		if dist <= nova_radius and enemy.has_method("take_damage"):
			enemy.take_damage(nova_damage * owner_node.get_stat(&"damage"))
