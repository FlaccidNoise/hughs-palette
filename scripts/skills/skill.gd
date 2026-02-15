class_name Skill
extends Resource

## Base class for all skills. Subclass and override activate().

@export var skill_name: String = "Unnamed"
@export var cooldown: float = 1.0
@export var icon_color: Color = Color.WHITE


## Called by SkillManager when the skill fires.
## owner_node: the Player node. target_pos: world position (mouse projected to ground).
func activate(_owner_node: CharacterBody3D, _target_pos: Vector3) -> void:
	pass
