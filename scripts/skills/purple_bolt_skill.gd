class_name PurpleBoltSkill
extends Skill

var _projectile_scene: PackedScene = preload("res://scenes/spells/purple_projectile.tscn")


func _init() -> void:
	skill_name = "Venom Bolt"
	cooldown = 7.0
	icon_color = Color(0.6, 0.1, 0.9)
	cast_sound = "spell_cast_purple"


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
