class_name CrimsonMeteorSkill
extends Skill

## Red T3 — Crimson Meteor. Implements spell-system-design.md Red Tier 3.
##
## Aim at a location — a meteor of red paint drops from above after a 0.5s
## delay. Big impact crater, heavy AoE. Requires predicting enemy movement.

var _meteor_scene: PackedScene = preload("res://scenes/spells/meteor_strike.tscn")


func _init() -> void:
	skill_name = "Crimson Meteor"
	color = &"red"
	cooldown = 5.0
	icon_color = Color(0.85, 0.05, 0.05)
	# Click-location impact point — Medium (controller-input.md §2.2).
	max_range = RANGE_MEDIUM
	target_filter = TargetFilter.ENEMY


## Spawn a meteor strike telegraph at the target point.
func activate(owner_node: CharacterBody3D, ctx: CastContext) -> void:
	var strike := _meteor_scene.instantiate() as Node3D
	owner_node.get_tree().current_scene.add_child(strike)

	# Place on ground plane
	strike.global_position = Vector3(ctx.target_pos.x, 0.0, ctx.target_pos.z)

	if strike.has_method("setup"):
		strike.setup(damage_scale(owner_node))
