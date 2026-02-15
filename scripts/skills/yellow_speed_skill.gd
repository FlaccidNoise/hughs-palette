class_name YellowSpeedSkill
extends Skill

const YELLOW_COLOR := Color(0.95, 0.85, 0.1, 1.0)
const PAINT_RADIUS := 5.0


func _init() -> void:
	skill_name = "Speed Splat"
	cooldown = 8.0
	icon_color = Color(0.95, 0.85, 0.1)


func activate(owner_node: CharacterBody3D, _target_pos: Vector3) -> void:
	if PaintManager:
		PaintManager.splatter(owner_node.global_position, YELLOW_COLOR, PAINT_RADIUS)
