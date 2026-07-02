class_name QuickCoatSkill
extends Skill

## Orange T1 — Quick Coat (docs/spell-system-design.md)
## Instant self-buff: stamps orange paint at player feet and applies a
## temporary attack speed boost. No direct damage — the value is the buff.

@export var paint_radius: float = 2.5
@export var attack_speed_multiplier: float = 1.5
@export var buff_duration: float = 4.0

const ORANGE_COLOR := Color(0.95, 0.62, 0.04, 1.0)
const BUFF_SOURCE := &"quick_coat"


func _init() -> void:
	skill_name = "Quick Coat"
	cooldown = 8.0
	icon_color = Color(0.95, 0.62, 0.04)


## Stamps orange paint at the player's position and grants a timed attack
## speed buff. If already active, re-applying refreshes the duration.
func activate(owner_node: CharacterBody3D, _target_pos: Vector3) -> void:
	# Paint orange at feet
	if PaintManager:
		PaintManager.stamp(owner_node.global_position, ORANGE_COLOR, paint_radius)

	# Remove any previous Quick Coat modifier before re-applying
	owner_node.remove_modifiers(BUFF_SOURCE)
	owner_node.add_modifier(&"attack_speed", BUFF_SOURCE, &"multiply", attack_speed_multiplier)

	# Schedule removal after duration
	owner_node.get_tree().create_timer(buff_duration).timeout.connect(
		func() -> void:
			if is_instance_valid(owner_node):
				owner_node.remove_modifiers(BUFF_SOURCE)
	)
