class_name ToxicLobSkill
extends Skill

## Purple T1 — Toxic Lob. Implements spell-system-design.md Purple Tier 1.
##
## Fires a vial of restorative poison at the target point. The design calls for
## an ARC that clears obstacles and lands at the reticle; this build still
## throws it flat along the aim direction — the arc solver is unimplemented.
## Escalated to game-designer / lead-programmer.

var _projectile_scene: PackedScene = preload("res://scenes/spells/purple_projectile.tscn")


func _init() -> void:
	skill_name = "Toxic Lob"
	color = &"purple"
	cooldown = 7.0
	icon_color = Color(0.6, 0.1, 0.9)
	cast_sound = "spell_cast_purple"
	# Click-location landing point — Medium (controller-input.md §2.2).
	max_range = RANGE_MEDIUM
	target_filter = TargetFilter.ENEMY


func activate(owner_node: CharacterBody3D, ctx: CastContext) -> void:
	_play_cast_sound(owner_node.global_position)
	var projectile := _projectile_scene.instantiate() as Node3D
	owner_node.get_tree().current_scene.add_child(projectile)
	projectile.global_position = owner_node.global_position + Vector3(0, 0.5, 0)

	if projectile.has_method("setup"):
		projectile.setup(ctx.aim_dir, damage_scale(owner_node))
