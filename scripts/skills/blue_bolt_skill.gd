class_name BlueBoltSkill
extends Skill

## Blue T1 — Frost Spray (docs/spell-system-design.md)
## Fires a cone of icy blue projectiles toward the cursor.
## Pure crowd control: no direct damage, applies slow to all enemies hit.
## Paints a fan-shaped area of blue on impact.

@export var projectile_count: int = 5
@export var cone_angle_deg: float = 60.0
@export var projectile_lifetime: float = 0.4  # Short lifetime = short range

var _projectile_scene: PackedScene = preload("res://scenes/spells/blue_projectile.tscn")


func _init() -> void:
	skill_name = "Frost Spray"
	cooldown = 4.0
	icon_color = Color(0.27, 0.67, 0.95)


## Fires [projectile_count] blue projectiles spread evenly across [cone_angle_deg]
## centered on the player-to-cursor direction. Each projectile applies slow on hit.
func activate(owner_node: CharacterBody3D, target_pos: Vector3) -> void:
	var aim_dir := (target_pos - owner_node.global_position)
	aim_dir.y = 0.0
	if aim_dir.length_squared() < 0.001:
		aim_dir = Vector3.FORWARD
	aim_dir = aim_dir.normalized()

	var half_cone := deg_to_rad(cone_angle_deg * 0.5)
	var spawn_pos := owner_node.global_position + Vector3(0.0, 0.5, 0.0)

	for i in projectile_count:
		# Distribute angles evenly across the full cone
		var t: float = 0.5 if projectile_count == 1 else float(i) / float(projectile_count - 1)
		var angle := lerpf(-half_cone, half_cone, t)
		var spread_dir := aim_dir.rotated(Vector3.UP, angle)

		var projectile := _projectile_scene.instantiate() as Node3D
		owner_node.get_tree().current_scene.add_child(projectile)
		projectile.global_position = spawn_pos

		# Override lifetime for short range; base_damage stays 0 (CC only, not damage)
		if "lifetime" in projectile:
			projectile.lifetime = projectile_lifetime

		if projectile.has_method("setup"):
			projectile.setup(spread_dir, owner_node.get_stat(&"damage"))
