class_name FrostSpraySkill
extends Skill

## Blue T1 — Frost Spray. Implements spell-system-design.md Blue Tier 1.
##
## Sprays a cone of icy blue projectiles along the aim direction. Pure crowd
## control: no direct damage, applies slow to every enemy hit. Paints a
## fan-shaped area of blue on impact.

@export var projectile_count: int = 5
@export var cone_angle_deg: float = 60.0
@export var projectile_lifetime: float = 0.4  # Short lifetime = short range

var _projectile_scene: PackedScene = preload("res://scenes/spells/blue_projectile.tscn")


func _init() -> void:
	skill_name = "Frost Spray"
	color = &"blue"
	cooldown = 4.0
	icon_color = Color(0.27, 0.67, 0.95)
	# Cone — Short (controller-input.md §2.2).
	max_range = RANGE_SHORT
	target_filter = TargetFilter.ENEMY


## Fires [projectile_count] blue projectiles spread evenly across
## [cone_angle_deg], centered on the cast's aim direction.
func activate(owner_node: CharacterBody3D, ctx: CastContext) -> void:
	var half_cone := deg_to_rad(cone_angle_deg * 0.5)
	var spawn_pos := owner_node.global_position + Vector3(0.0, 0.5, 0.0)

	for i in projectile_count:
		# Distribute angles evenly across the full cone
		var t: float = 0.5 if projectile_count == 1 else float(i) / float(projectile_count - 1)
		var angle := lerpf(-half_cone, half_cone, t)
		var spread_dir := ctx.aim_dir.rotated(Vector3.UP, angle)

		var projectile := _projectile_scene.instantiate() as Node3D
		owner_node.get_tree().current_scene.add_child(projectile)
		projectile.global_position = spawn_pos

		# Override lifetime for short range; base_damage stays 0 (CC only, not damage)
		if "lifetime" in projectile:
			projectile.lifetime = projectile_lifetime

		if projectile.has_method("setup"):
			projectile.setup(spread_dir, damage_scale(owner_node))
