class_name IceWallSkill
extends Skill

## Blue T2 — Ice Wall. Implements spell-system-design.md Blue Tier 2.
##
## Raises a wall of ice at the target point, perpendicular to the aim
## direction. Blocks enemy movement for [wall_duration] seconds, then
## shatters. Paints a line of blue beneath the wall on spawn.

@export var wall_duration: float = 5.0
@export var paint_line_half_length: float = 3.0  # Half-length of blue paint line
@export var paint_line_width: float = 0.8
@export var paint_stamp_radius: float = 1.2  # Radius per stamp along the line
@export var paint_stamp_count: int = 5       # Number of stamps along the line

var _wall_scene: PackedScene = preload("res://scenes/spells/ice_wall.tscn")


func _init() -> void:
	skill_name = "Ice Wall"
	color = &"blue"
	cooldown = 10.0
	icon_color = Color(0.27, 0.67, 0.95)
	# Click-location placement — Medium (controller-input.md §2.2).
	max_range = RANGE_MEDIUM
	target_filter = TargetFilter.NONE


## Spawns a wall construct at the target point, oriented perpendicular to the
## aim direction so the wall faces the player.
func activate(owner_node: CharacterBody3D, ctx: CastContext) -> void:
	# Wall faces the player — rotate aim 90° to get the wall's long axis
	var wall_facing := ctx.aim_dir.rotated(Vector3.UP, PI * 0.5)

	var wall := _wall_scene.instantiate() as Node3D
	owner_node.get_tree().current_scene.add_child(wall)

	var spawn_pos := ctx.target_pos
	spawn_pos.y = 0.0
	wall.global_position = spawn_pos
	wall.look_at(spawn_pos + wall_facing, Vector3.UP)

	if wall.has_method("setup"):
		wall.setup(wall_duration)

	# Paint a line of blue along the wall's footprint
	_paint_wall_footprint(spawn_pos, wall_facing)


func _paint_wall_footprint(center: Vector3, wall_axis: Vector3) -> void:
	if not PaintManager:
		return
	var blue := Color(0.27, 0.67, 0.95, 1.0)
	for i in paint_stamp_count:
		var t: float = float(i) / float(paint_stamp_count - 1)
		var offset := wall_axis * lerpf(-paint_line_half_length, paint_line_half_length, t)
		PaintManager.stamp(
			center + offset, blue, paint_stamp_radius, PaintManager.PaintColor.BLUE
		)
