class_name EmberVolleySkill
extends Skill

## Orange T4 — Ember Volley. Implements spell-system-design.md Orange Tier 4.
##
## Throws a cluster of 5 orange paint grenades in a 60° spread arc centered
## on the aim direction. Each grenade bounces once before exploding, creating
## overlapping orange buff zones. Enemies caught in explosions take damage.

@export var projectile_count: int = 5
@export var spread_degrees: float = 60.0
@export var launch_speed: float = 14.0
@export var launch_angle_degrees: float = 35.0  # Upward arc angle at launch

var _projectile_scene: PackedScene = preload("res://scenes/spells/ember_projectile.tscn")


func _init() -> void:
	skill_name = "Ember Volley"
	color = &"orange"
	cooldown = 9.0
	icon_color = Color(1.0, 0.62, 0.26)
	# Scatter cone centered on the aim direction — Medium (controller-input.md §2.2).
	max_range = RANGE_MEDIUM
	target_filter = TargetFilter.ENEMY


## Fire [projectile_count] grenades spread across [spread_degrees] arc, centered
## on the cast's aim direction.
func activate(owner_node: CharacterBody3D, ctx: CastContext) -> void:
	var aim_dir := ctx.aim_dir
	var damage_mult: float = damage_scale(owner_node)
	var half_spread: float = deg_to_rad(spread_degrees * 0.5)
	var launch_up: float = sin(deg_to_rad(launch_angle_degrees))
	var launch_forward: float = cos(deg_to_rad(launch_angle_degrees))

	for i: int in projectile_count:
		# Evenly distribute across the spread arc
		var t: float = float(i) / float(projectile_count - 1) if projectile_count > 1 else 0.5
		var yaw_offset: float = lerpf(-half_spread, half_spread, t)

		# Rotate aim_dir by yaw_offset around Y axis
		var spread_dir: Vector3 = aim_dir.rotated(Vector3.UP, yaw_offset)

		# Build launch velocity: horizontal component + upward arc
		var launch_vel: Vector3 = Vector3(
			spread_dir.x * launch_forward,
			launch_up,
			spread_dir.z * launch_forward
		) * launch_speed

		var projectile := _projectile_scene.instantiate() as Node3D
		owner_node.get_tree().current_scene.add_child(projectile)
		projectile.global_position = owner_node.global_position + Vector3(0.0, 0.6, 0.0)

		if projectile.has_method("setup"):
			projectile.setup(launch_vel, damage_mult)
