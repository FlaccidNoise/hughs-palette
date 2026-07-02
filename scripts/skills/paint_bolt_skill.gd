class_name PaintBoltSkill
extends Skill

var _projectile_scene: PackedScene = preload("res://scenes/spells/red_projectile.tscn")


func _init() -> void:
	skill_name = "Paint Bolt"
	cooldown = 0.5
	icon_color = Color(0.9, 0.2, 0.1)
	cast_sound = "spell_cast_red"


func activate(owner_node: CharacterBody3D, target_pos: Vector3) -> void:
	_play_cast_sound(owner_node.global_position)
	var projectile := _projectile_scene.instantiate() as Node3D
	owner_node.get_tree().current_scene.add_child(projectile)
	projectile.global_position = owner_node.global_position + Vector3(0, 0.5, 0)

	var direction := (target_pos - owner_node.global_position).normalized()
	direction.y = 0.0
	direction = direction.normalized()

	if projectile.has_method("setup"):
		projectile.setup(direction, owner_node.get_stat(&"damage"))
