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
	cooldown = 1.2
	icon_color = Color(0.9, 0.1, 0.1)


## Fire a bouncing red bolt toward target_pos.
func activate(owner_node: CharacterBody3D, target_pos: Vector3) -> void:
	var projectile := _projectile_scene.instantiate() as Node3D
	owner_node.get_tree().current_scene.add_child(projectile)
	projectile.global_position = owner_node.global_position + Vector3(0.0, 0.5, 0.0)

	var direction := (target_pos - owner_node.global_position)
	direction.y = 0.0
	direction = direction.normalized()

	if projectile.has_method("setup"):
		projectile.setup(direction, owner_node.get_stat(&"damage"))
