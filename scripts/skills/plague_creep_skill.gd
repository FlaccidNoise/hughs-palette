class_name PlagueCreepSkill
extends Skill

## Purple T2 — Plague Creep. Implements spell-system-design.md Purple Tier 2.
##
## Places a small purple puddle at target_pos that grows outward automatically
## over several seconds. Corrupted enemies standing in it take continuous
## restoration ticks. Set it and forget it — the cure spreads on its own.

var _zone_scene: PackedScene = preload("res://scenes/spells/plague_zone.tscn")


func _init() -> void:
	skill_name = "Plague Creep"
	color = &"purple"
	cooldown = 10.0
	icon_color = Color(0.65, 0.12, 0.92)
	# Click-location seed — Medium (controller-input.md §2.2).
	max_range = RANGE_MEDIUM
	target_filter = TargetFilter.NONE


## Spawn an expanding purple DoT zone at the target point.
func activate(owner_node: CharacterBody3D, ctx: CastContext) -> void:
	var zone := _zone_scene.instantiate() as Node3D
	owner_node.get_tree().current_scene.add_child(zone)
	zone.global_position = Vector3(ctx.target_pos.x, 0.0, ctx.target_pos.z)

	# Scale DoT with player damage stat
	if zone is PlagueZone:
		(zone as PlagueZone).dot_dps *= damage_scale(owner_node)
