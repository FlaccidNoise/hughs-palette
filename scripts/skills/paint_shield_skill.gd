class_name PaintShieldSkill
extends Skill


func _init() -> void:
	skill_name = "Paint Shield"
	cooldown = 8.0
	icon_color = Color(0.2, 0.8, 0.3)


func activate(owner_node: CharacterBody3D, _target_pos: Vector3) -> void:
	print("[PaintShield] Activated at %s (stub)" % owner_node.global_position)
