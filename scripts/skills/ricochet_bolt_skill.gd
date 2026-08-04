class_name RicochetBoltSkill
extends Skill

## Red T2 — Ricochet Bolt. Implements spell-system-design.md Red Tier 2.
##
## Fires a heavy red bolt that bounces off walls (up to 3 bounces) and
## pierces through enemies. Each bounce increases restoration power by 25%.
## Paints red at every impact point.

var _projectile_scene: PackedScene = preload("res://scenes/spells/ricochet_projectile.tscn")


func _init() -> void:
	skill_name = "Ricochet Bolt"
	color = &"red"
	cooldown = 3.0
	icon_color = Color(0.9, 0.1, 0.1)
	# Aim-direction projectile — Long (controller-input.md §2.2).
	max_range = RANGE_LONG
	target_filter = TargetFilter.ENEMY


## Fire a bouncing red bolt along the aim direction.
func activate(owner_node: CharacterBody3D, ctx: CastContext) -> void:
	var projectile := _projectile_scene.instantiate() as Node3D
	owner_node.get_tree().current_scene.add_child(projectile)
	projectile.global_position = owner_node.global_position + Vector3(0.0, 0.5, 0.0)

	if projectile.has_method("setup"):
		projectile.setup(ctx.aim_dir, damage_scale(owner_node))
