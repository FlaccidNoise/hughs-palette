class_name SplatShotSkill
extends Skill

## Red T1 — Splat Shot. Implements spell-system-design.md Red Tier 1.
##
## Fires a red paintball in a straight line along the aim direction. Small
## explosion on impact, paints a small circle, single target.

var _projectile_scene: PackedScene = preload("res://scenes/spells/red_projectile.tscn")


func _init() -> void:
	skill_name = "Splat Shot"
	color = &"red"
	cooldown = 0.5
	icon_color = Color(0.9, 0.2, 0.1)
	cast_sound = "spell_cast_red"
	# Aim-direction projectile — Long (controller-input.md §2.2).
	max_range = RANGE_LONG
	target_filter = TargetFilter.ENEMY


func activate(owner_node: CharacterBody3D, ctx: CastContext) -> void:
	_play_cast_sound(owner_node.global_position)
	var projectile := _projectile_scene.instantiate() as Node3D
	owner_node.get_tree().current_scene.add_child(projectile)
	projectile.global_position = owner_node.global_position + Vector3(0, 0.5, 0)

	if projectile.has_method("setup"):
		projectile.setup(ctx.aim_dir, damage_scale(owner_node))
