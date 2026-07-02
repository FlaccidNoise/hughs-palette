class_name GreenHealSkill
extends Skill

const GREEN_COLOR := Color(0.1, 0.85, 0.2, 1.0)
const PAINT_RADIUS := 6.0


func _init() -> void:
	skill_name = "Heal Splat"
	cooldown = 10.0
	icon_color = Color(0.2, 0.8, 0.3)
	cast_sound = "spell_cast_green"


func activate(owner_node: CharacterBody3D, _target_pos: Vector3) -> void:
	_play_cast_sound(owner_node.global_position)
	if PaintManager:
		PaintManager.splatter(owner_node.global_position, GREEN_COLOR, PAINT_RADIUS)
