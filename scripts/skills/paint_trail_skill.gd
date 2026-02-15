class_name PaintTrailSkill
extends Skill


func _init() -> void:
	skill_name = "Paint Trail"
	cooldown = 6.0
	icon_color = Color(0.9, 0.7, 0.1)


func activate(owner_node: CharacterBody3D, _target_pos: Vector3) -> void:
	print("[PaintTrail] Activated at %s (stub)" % owner_node.global_position)
